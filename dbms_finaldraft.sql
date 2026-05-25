
drop database if exists voting2;
create database voting2;
use voting2;

drop procedure if exists register_user;
drop procedure if exists login_user;
drop procedure if exists cast_vote;
drop procedure if exists get_groups;
drop procedure if exists get_profile;
drop procedure if exists get_results;
drop procedure if exists get_winner;
drop procedure if exists reset_votes;
drop procedure if exists list_users;
drop procedure if exists list_login_attempts;
drop view if exists ranked_results;
drop view if exists view_groups;
drop table if exists login_attempts;
drop table if exists vote_history;
drop table if exists failed_registrations;
drop table if exists users;

create table users (
    id int auto_increment primary key,
    name varchar(255) not null,
    mobile varchar(15) not null unique,
    address text,
    password_hash varchar(255) not null,
    photo varchar(255),
    role tinyint not null,      
    status tinyint default 0,     
    votes int default 0,          
    voted_at datetime null,
    created_at datetime default current_timestamp
);

create table failed_registrations (
    id int auto_increment primary key,
    mobile varchar(15),
    failed_reason varchar(255),
    failed_at datetime default current_timestamp
);

create table login_attempts (
    id int auto_increment primary key,
    mobile varchar(15),
    success tinyint not null,   
    reason varchar(255),
    attempt_time datetime default current_timestamp
);

create table vote_history (
    id int auto_increment primary key,
    voter_id int not null,
    voter_name varchar(255),
    group_id int not null,
    group_name varchar(255),
    votes int not null,       
    voted_at datetime default current_timestamp
);

create view view_groups as
select id, name, photo, votes
from users
where role = 1;

create view ranked_results as
select id, name, votes,
       dense_rank() over (order by votes desc) as rank_position
from users
where role = 1;

insert into users (name, mobile, address, password_hash, photo, role)
values
('voter one', '9000000001', 'jaipur', sha2('vpass1',256), 'v1.jpg', 0),
('voter two', '9000000002', 'mumbai', sha2('vpass2',256), 'v2.jpg', 0),
('group a', '8000000001', 'delhi', sha2('gpass1',256), 'g1.jpg', 1),
('group b', '8000000002', 'chennai', sha2('gpass2',256), 'g2.jpg', 1),
('group c', '8000000003', 'kolkata', sha2('gpass3',256), 'g3.jpg', 1);


delimiter $$
create procedure register_user(
    in p_name varchar(255),
    in p_mobile varchar(15),
    in p_address text,
    in p_password varchar(255),
    in p_photo varchar(255),
    in p_role tinyint
)
begin
    declare exit handler for sqlexception
    begin
        rollback;
        select 'registration failed due to database error' as message;
    end;

    if p_name is null or trim(p_name) = '' then
        select 'name required' as message;
    else
        if p_mobile is null or trim(p_mobile) = '' then
            select 'mobile required' as message;
        else
            if p_password is null or trim(p_password) = '' then
                select 'password required' as message;
            else
                if p_role not in (0,1) then
                    select 'invalid role' as message;
                else
                    if (select count(*) from users where mobile = p_mobile) > 0 then
                        insert into failed_registrations(mobile, failed_reason) values (p_mobile, 'duplicate mobile on register');
                        select 'mobile already registered' as message;
                    else
                        start transaction;
                            insert into users (name, mobile, address, password_hash, photo, role)
                            values (p_name, p_mobile, p_address, sha2(p_password,256), p_photo, p_role);
                        commit;
                        select * from users where id = last_insert_id();
                    end if;
                end if;
            end if;
        end if;
    end if;
end $$
delimiter ;


delimiter $$
create procedure login_user(
    in p_mobile varchar(15),
    in p_password varchar(255),
    in p_role tinyint
)
begin
    declare exit handler for sqlexception
    begin
        insert into login_attempts(mobile, success, reason) values (p_mobile, 0, 'database error');
        select 'login failed due to database error' as message;
    end;

    if (select count(*) from users where mobile = p_mobile and role = p_role) = 0 then
        insert into login_attempts(mobile, success, reason) values (p_mobile, 0, 'invalid mobile or role');
        select 'invalid mobile or role' as message;
    else
        if (select count(*) from users where mobile = p_mobile 
             and password_hash = sha2(p_password,256)
             and role = p_role) = 0 then
            insert into login_attempts(mobile, success, reason) values (p_mobile, 0, 'incorrect password');
            select 'incorrect password' as message;
        else
            insert into login_attempts(mobile, success, reason) values (p_mobile, 1, 'login successful');
            select * from users where mobile = p_mobile and role = p_role;
        end if;
    end if;
end $$
delimiter ;


delimiter $$
create procedure cast_vote(
    in p_voter_id int,
    in p_group_id int
)
begin
    declare exit handler for sqlexception
    begin
        rollback;
        select 'voting failed due to database error, rolled back' as message;
    end;

    if (select count(*) from users where id = p_voter_id) = 0 then
        select 'voter not found' as message;
    else
        if (select role from users where id = p_voter_id) != 0 then
            select 'provided id is not a voter' as message;
        else
            if (select status from users where id = p_voter_id) = 1 then
                select 'voter has already voted' as message;
            else
                if (select count(*) from users where id = p_group_id) = 0 then
                    select 'group not found' as message;
                else
                    if (select role from users where id = p_group_id) != 1 then
                        select 'provided id is not a group' as message;
                    else
                        start transaction;
                            update users set status = 1, voted_at = current_timestamp where id = p_voter_id;
                            update users set votes = votes + 1 where id = p_group_id;

                            insert into vote_history(voter_id, voter_name, group_id, group_name, votes, voted_at)
                            select u1.id, u1.name, u2.id, u2.name, u2.votes, current_timestamp
                            from users u1 cross join users u2
                            where u1.id = p_voter_id and u2.id = p_group_id;
                        commit;
                        select 'vote recorded' as message;
                    end if;
                end if;
            end if;
        end if;
    end if;
end $$
delimiter ;

delimiter $$
create procedure get_profile(
    in p_user_id int
)
begin
    declare exit handler for sqlexception
    begin
        select 'profile retrieval failed due to database error' as message;
    end;

    if (select count(*) from users where id = p_user_id) = 0 then
        select 'user not found' as message;
    else
        select id, name, mobile, address, role,
               case when status = 1 then 'voted' else 'not voted' end as vote_status,
               votes, photo, voted_at, created_at
        from users
        where id = p_user_id;
    end if;
end $$
delimiter ;

delimiter $$
create procedure get_groups()
begin
    declare continue handler for sqlexception
    begin
        select 'warning: error occurred while fetching groups' as message;
    end;

    select id, name, mobile, address, votes, photo from users where role = 1 order by votes desc, name;
end $$
delimiter ;

delimiter $$
create procedure get_results()
begin
    declare continue handler for sqlexception
    begin
        select 'warning: error occurred while fetching results' as message;
    end;

    select id, name as party, votes as total_votes from users where role = 1 order by votes desc, name;
end $$
delimiter ;


delimiter $$
create procedure get_winner()
begin
    declare exit handler for sqlexception
    begin
        select 'winner detection failed due to database error' as message;
    end;

    select name, votes from users
    where role = 1 and votes = (select ifnull(max(votes),0) from users where role = 1);
end $$
delimiter ;


delimiter $$
create procedure reset_votes()
begin
    declare exit handler for sqlexception
    begin
        rollback;
        select 'reset failed due to database error' as message;
    end;

    start transaction;
        update users set votes = 0 where role = 1;
        update users set status = 0, voted_at = null where role = 0;
        truncate table vote_history;
        truncate table login_attempts;
        truncate table failed_registrations;
    commit;

    select 'reset completed' as message;
end $$
delimiter ;


delimiter $$
create procedure list_users()
begin
    declare continue handler for sqlexception
    begin
        select 'warning: error occurred while listing users' as message;
    end;

    select id, name, mobile, role, status, votes, voted_at, created_at from users order by id;
end $$
delimiter ;


delimiter $$
create procedure list_login_attempts()
begin
    select id, mobile, success, reason, attempt_time from login_attempts order by attempt_time desc limit 100;
end $$
delimiter ;

